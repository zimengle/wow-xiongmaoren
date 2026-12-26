local _, M = ...
local route={
    RAID="RAID", RAID_LEADER="RAID", RAID_WARNING="RAID",
    PARTY="PARTY", PARTY_LEADER="PARTY", GUILD="GUILD", OFFICER="OFFICER",
    SAY="SAY", YELL="YELL", SYSTEM="SYSTEM", INSTANCE_CHAT="INSTANCE_CHAT",
    INSTANCE_CHAT_LEADER="INSTANCE_CHAT", WHISPER="WHISPER", WHISPER_INFORM="WHISPER",
    BN_WHISPER="WHISPER", BN_WHISPER_INFORM="WHISPER", CHANNEL="CHANNEL"
}
local receipts={LOOT="物品拾取",MONEY="金钱",CURRENCY="货币"}
local factions={BG_SYSTEM_ALLIANCE="联盟",BG_SYSTEM_HORDE="部落",BG_SYSTEM_NEUTRAL="中立"}
local topics={
    COMBAT_XP_GAIN="经验",SKILL="技能",TRADESKILLS="专业",COMBAT_FACTION_CHANGE="声望",
    COMBAT_HONOR_GAIN="荣誉",ACHIEVEMENT="成就",GUILD_ACHIEVEMENT="成就",
    RAID_BOSS_EMOTE="首领",RAID_BOSS_WHISPER="首领",COMBAT_MISC_INFO="战斗",
    BG_SYSTEM_ALLIANCE="战场",BG_SYSTEM_HORDE="战场",BG_SYSTEM_NEUTRAL="战场",AFK="离开",DND="勿扰",
    MONSTER_SAY="怪物",MONSTER_EMOTE="怪物",MONSTER_YELL="怪物",MONSTER_WHISPER="怪物",MONSTER_PARTY="怪物",
    TARGETICONS="标记",OPENING="开启",PET_INFO="宠物",PING="信号",
    BN_INLINE_TOAST_ALERT="战网",BN_INLINE_TOAST_BROADCAST="战网",BN_INLINE_TOAST_BROADCAST_INFORM="战网",
}
for suffix in pairs(topics) do route[suffix]="SYSTEM" end
for suffix in pairs(receipts) do route[suffix]="SYSTEM" end
M.routes=route

-- Some client branches add their own text event for collecting a look.
-- Only accept appearance notifications, never arbitrary chat channels.
function M.registerAppearanceRoutes()
    local routes={}
    for key,events in pairs(ChatTypeGroup or {}) do
        if type(key)=="string" and type(events)=="table" and
            (key:find("TRANSMOG",1,true) or key:find("APPEARANCE",1,true) or key=="COLLECTION") then
            for _,event in ipairs(events) do
                local suffix=type(event)=="string" and event:match("^CHAT_MSG_([A-Z_]+)$")
                if suffix and not route[suffix] and
                    (suffix:find("TRANSMOG") or suffix:find("APPEARANCE") or suffix:find("COLLECTION"))
                    and M.read(C_EventUtils and C_EventUtils.IsEventValid,event)~=false then
                    route[suffix],topics[suffix]="SYSTEM","外观"
                    routes[#routes+1]=event
                end
            end
        end
    end
    return routes
end
local seen,queue,cursor={},{},0
function M.resetChatLines()
    seen,queue,cursor={},{},0
end
function M.duplicateLine(event,line)
    if type(line)~="number" or line<=0 then return false end
    local key=event..":"..line
    if seen[key] then return true end
    cursor=cursor%512+1
    if queue[cursor] then seen[queue[cursor]]=nil end
    queue[cursor],seen[key]=key,true
    return false
end

function M.preview(m,t)
    if m.groupOut then return "[邀请] "..M.Groups.deliveryLabel(m) end
    if m.groupInvite then return "[群聊邀请] "..m.groupInvite.title end
    if t.kind=="WHISPER" or m.system then return M.bubbleText(m) end
    return (m.isSelf and "我" or m.sender).."  "..M.mediaPreview(m.message)
end

local function visible(t,m)
    local active=(M.active==t.id or (t.kind=="SYSTEM" and M.NoticeHistory.kind~=nil)) and M.ui.root:IsVisible()
    -- A sticky native target can open while the player is just typing a
    -- command. Only a live, unobscured timeline counts as watching chat.
    local watching=active and not M.autoCompact and not M.Live.view and not M.ui.dialog:IsShown() and not M.NoticeHistory.kind
        and M.mode~="stars" and M.ui.find:GetText()=="" and not (M.lootOnly and not m.loot)
        and (M.active~=t.id or (M.offset==0 and (M.scrollPixels or 0)==0))
    return active,watching
end

local function deliver(t,m,active,watching)
    local key=t.kind=="SYSTEM" and M.Notices.key(m)
    local mode=key and M.Notices.mode(key) or 2
    if mode==0 then
        if key=="无效目标回执" then
            M.counters["已过滤服务回执"]=(M.counters["已过滤服务回执"] or 0)+1
        end
        return
    end
    local quiet=mode==1
    if m.topic then M.Activity.onNotice(m) end
    local game=t.kind=="SYSTEM"
    local priority=not game and not quiet and M.Overlay:priority(t,m,watching)
    m.notice=priority and true or nil
    -- Reading another conversation or hovering the feed does not mark SYSTEM read.
    local shared=game and M.active~=t.id
    m.isUnread=not quiet and (m.notice or ((m.selfTell or not m.isSelf) and (shared or not watching)))
    M.append(t,m,quiet)
    -- Player notification preferences never mute, move or ring game text.
    local rolling=game and not quiet and M.LootFeed:available()
    if rolling then
        M.LootFeed:received(m)
    elseif priority then
        M.Overlay:push(t,m,priority)
        M.Sound:notify(t,m)
    end
    if active and M.active==t.id and (not M.lootOnly or m.loot) and (M.offset>0 or (M.scrollPixels or 0)>0) and M.mode~="stars" and M.ui.find:GetText()=="" then
        M.offset=M.offset+1
    end
    if not M.db.hidden or rolling or (m.isUnread and not t.muted and M.db.alerts and
        (M.db.overlay.chip or M.db.overlay.bar)) then M.invalidate(active) end
end

function M.moneyNotice(delta)
    local t=M.db.threads.SYSTEM
    if not t then return end
    local m={channel="SYSTEM",conversationId=t.id,sender="金钱",loot="MONEY",
        topic=delta>0 and "收入" or "支出",message=M.Loot.moneyText(delta),
        system=true,isSelf=false,timestamp=time()}
    M.counters.MONEY=(M.counters.MONEY or 0)+1
    deliver(t,m,visible(t,m))
end

-- Only verified game loot APIs supply preview rows. They do not acknowledge
-- a native send or imply that anyone received an item.
function M.lootPreview(text)
    local t=M.db.threads.SYSTEM
    if not t or type(text)~="string" or text=="" or #text>4096 then return end
    local m={channel="SYSTEM",conversationId=t.id,sender="掉落预览",message=text,
        timestamp=time(),isSelf=false,system=true,loot="PREVIEW"}
    M.Activity.inspect(text)
    deliver(t,m,visible(t,m))
end

function M.levelNotice(level)
    local t=M.db.threads.SYSTEM
    local m={channel="SYSTEM",conversationId=t.id,sender="等级",message="你升到了 "..level.." 级",
        topic="等级",timestamp=time(),isSelf=false,system=true}
    deliver(t,m,visible(t,m))
end

local function receipt(t,kind,limited)
    local key=t and t.name==M.ChannelBar.world and "world" or kind
    if key=="OFFICER" then key="GUILD" end
    local all=M.Live.stats
    local s=all[key]
    if not s then s={regular=0,live=0,popups=0} all[key]=s end
    if limited then s.live=s.live+1 else s.regular=s.regular+1 end
    return s
end

function M.receive(event,...)
    local suffix=event:sub(10)
    local kind=route[suffix]
    if not kind then return end
    -- Crafting broadcasts can arrive in bursts. Do not let them evict
    -- real loot/rolls from SYSTEM, or suppress chat containing similar text.
    if suffix=="TRADESKILLS" and M.Notices.mode("专业")==0 then return end
    local bn=suffix=="BN_WHISPER" or suffix=="BN_WHISPER_INFORM"
    -- Argument 16 only controls the sender in the cinematic letterbox.
    local rawBody,rawPeer,language,display,_,_,zone,index,base,_,line,guid,accountID=...
    local hiddenBody,hiddenPeer=M.restricted(rawBody),M.restricted(rawPeer)
    local body,peer
    if not hiddenBody then body=rawBody end
    if not hiddenPeer then peer=rawPeer end
    guid,line=M.clean(guid),M.clean(line)
    local sys=kind=="SYSTEM"
    local limited=not sys and (hiddenBody or hiddenPeer)
    local outgoing=suffix=="WHISPER_INFORM" or suffix=="BN_WHISPER_INFORM"
    if suffix=="PING" and body=="" and type(peer)=="string" and peer~="" then body="发出了信号" end
    if bn then
        local direction=suffix=="BN_WHISPER" and "incoming" or "outgoing"
        M.BN[direction]=M.BN[direction]+1
        if limited then M.BN.restricted=M.BN.restricted+1 end
    end
    if M.duplicateLine(event,line) then
        if bn then M.BN.skipped=M.BN.skipped+1 end
        return
    end
    if line then M.Live.forgetLine(line) end
    -- Once a newer incoming tell exists, the game's reply command no
    -- longer belongs to any earlier row, even if this event is filtered.
    if kind=="WHISPER" and not outgoing then M.Live.latestUnknown=nil end
    if (not hiddenBody and (type(body)~="string" or body=="" or #body>4096))
        or (sys and hiddenBody)
        or (not sys and not bn and not hiddenPeer and (type(peer)~="string" or peer==""))
        or M.clean(language)=="Addon" then
        if bn then M.BN.skipped=M.BN.skipped+1 end
        return
    end
    if limited then
        local t
        if kind=="CHANNEL" then
            t=M.fromChannel(M.clean(index),M.clean(base),M.clean(display),M.clean(zone),true)
        elseif kind=="WHISPER" then
            -- Never infer the other party from the last open whisper.
            if bn then
                local id=M.clean(accountID)
                if type(id)~="number" or id<=0 then id=M.BN.resolve(peer) end
                if id then t=M.BN.thread(id,peer) end
            elseif type(peer)=="string" then t=M.private(peer) end
            if not t then t=M.Live.inbox end
        else t=M.db.threads[kind] end
        if not t then return end
        local stat=receipt(t,kind,true)
        local active,watching=visible(t,{})
        local own=outgoing or (guid and guid~="" and guid==M.playerGUID)
            or (not bn and type(peer)=="string" and M.key(peer)==M.key(M.player))
        if kind=="WHISPER" and t~=M.Live.inbox then
            if outgoing then M.nativeEcho(t)
            else
                M.lastPeer,M.lastWhisper=not bn and t.name or nil,t.id
            end
        end
        if outgoing and t~=M.Live.inbox then rawPeer="我发出" end
        if M.Live.push(t,suffix,rawPeer,rawBody,active,watching,own,line,guid) then stat.popups=stat.popups+1 end
        return
    end
    local topic=topics[suffix]
    if suffix=="BN_INLINE_TOAST_ALERT" then
        local text=M.BN.alert(body,peer,accountID)
        if text then body,peer=text,nil end
    end
    if suffix=="MONEY" or suffix=="SYSTEM" then
        local delta,duplicate=M.Loot.chatMoney(body,suffix=="SYSTEM")
        if duplicate then return end
        if delta then
            suffix="MONEY"
            topic=delta>0 and "收入" or "支出"
        end
    end
    if suffix=="SYSTEM" then
        topic=M.Activity.systemLine(body)
        if M.TeamTools.parseRoll(body) then M.Activity.track("roll") M.TeamTools:rollResult(body) end
    end
    local t
    if bn then
        t=M.BN.thread(M.clean(accountID),peer)
        if t then peer=t.name else M.BN.skipped=M.BN.skipped+1 end
    elseif kind=="CHANNEL" then t=M.fromChannel(M.clean(index),M.clean(base),M.clean(display),M.clean(zone))
    elseif kind=="WHISPER" then t=M.private(peer)
    else t=M.db.threads[kind] end
    if not t then return end
    local stat=not sys and receipt(t,kind)
    -- Forever delivers both events for a tell to yourself, in either order.
    -- Only the actual inbound event is a message. The outbound event still
    -- acknowledges the editor. Do not pair by body or discard repeated text.
    local selfTell=not bn and kind=="WHISPER" and M.key(peer)==M.key(M.player)
    M.counters[suffix]=(M.counters[suffix] or 0)+1
    if selfTell and outgoing then
        M.nativeEcho(t)
        return
    end
    local own=outgoing or (not bn and not sys and ((guid and guid~="" and guid==M.playerGUID)
        or M.key(peer)==M.key(M.player)))
    if not own and kind=="CHANNEL" and t.name==M.ChannelBar.world then
        M.worldReceived=(M.worldReceived or 0)+1
    end
    local sender=receipts[suffix] or topic or sys and "系统" or own and M.player or peer
    local unit=not sys and (not bn or own) and M.units[M.key(sender)]
    local class=unit and unit.class or nil
    if not class and not bn and not sys and guid and guid~="" and not outgoing then
        local _,token=M.read(GetPlayerInfoByGUID,guid)
        class=token
    end
    if own and (kind~="WHISPER" or outgoing) then M.nativeEcho(t) end
    local m={
        channel=sys and "SYSTEM" or suffix,loot=receipts[suffix] and suffix,conversationId=t.id,sender=sender,message=body,timestamp=time(),
        faction=factions[suffix],
        bnBroadcast=(suffix=="BN_INLINE_TOAST_BROADCAST" or suffix=="BN_INLINE_TOAST_BROADCAST_INFORM") or nil,
        senderClass=class,senderLevel=unit and unit.level,isSelf=own==true,
        topic=topic,actor=topics[suffix] and type(peer)=="string" and peer~="" and peer or nil,
        selfTell=selfTell or nil,
        leader=suffix:find("_LEADER",1,true)~=nil or suffix=="RAID_WARNING",
        mention=not sys and not own and M.Overlay:mentions(body),system=sys,
    }
    local active,watching=visible(t,m)
    if M.Ads.test(t,m) then
        m.ad,m.isUnread=true,false
        M.append(t,m)
        if active and M.redraw then M.invalidate(true) end
        return
    end
    if kind=="WHISPER" and not outgoing then
        t.class=class or t.class
        M.lastPeer,M.lastWhisper=not bn and peer or nil,t.id
    end
    if kind=="CHANNEL" then M.groupNotice(t,body,sender,M.clean(index),M.clean(base)) end
    M.Activity.inspect(body)
    deliver(t,m,active,watching)
    if stat and m.notice then stat.popups=stat.popups+1 end
end
