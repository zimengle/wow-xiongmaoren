-- Short session lists live outside the conversation store. Do not subscribe
-- to the unrestricted combat log or enable file logging on login.
local _,M=...
local A={events={},registered={},counts={},lists={combat={},emote={},channel={}}}
M.Activity=A
local E=A.events
function A.icon(n)
    return "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_"..n..":15|t"
end
function A.openPalette(_,key)
    if M.db.hidden then M.expand() end
    M.popup(key=="RightButton" and "actions" or "emoji")
end
local function readable(v)
    v=M.clean(v)
    if type(v)=="string" and v~="" and #v<=4096 then return v end
end
local function refresh()
    A.pending=nil
    local h=M.NoticeHistory
    if h.kind and A.lists[h.kind] and h.frame:IsVisible() then h:render() end
end
local function add(key,tag,text,sender)
    local rows=A.lists[key]
    local last=rows[#rows]
    if #rows>=150 then table.remove(rows,1) end
    rows[#rows+1]={seq=last and last.seq+1 or 1,tag=tag,message=text,sender=sender,timestamp=time()}
    if key=="combat" then M.Combat.changed()
    elseif M.NoticeHistory.kind==key and not A.pending then
        A.pending=true
        C_Timer.After(.25,refresh)
    end
end
local function combat(tag,text) add("combat",tag,text) end
A.recordCombat=combat
function A.combatState(entered)
    combat("战斗",entered and "进入战斗" or "脱离战斗")
    M.Combat.transition(entered)
end
function E.PLAYER_DEAD() combat("战斗","你已死亡") end
function E.ENCOUNTER_START(_,name)
    name=readable(name)
    if name then combat("首领","开始挑战  "..name) end
end
function E.ENCOUNTER_END(_,name,_,_,success)
    name,success=readable(name),M.clean(success)
    if name then combat("首领",(success==1 and "已击败  " or "战斗结束  ")..name) end
end
local hits={WOUND="受到伤害",HEAL="受到治疗",BLOCK="格挡",DODGE="躲闪",PARRY="招架",
    MISS="未命中",ABSORB="吸收",RESIST="抵抗",IMMUNE="免疫"}
function A.hit(origin,action,flag,amount)
    action,flag,amount=M.clean(action),M.clean(flag),M.clean(amount)
    local label=hits[action]
    if not label or type(amount)~="number" then return end
    if M.Combat.duplicate(origin,action,amount) then return end
    A.track(origin)
    combat(action=="HEAL" and "治疗" or "受击",label..(flag=="CRITICAL" and "（暴击）" or "")..
        ((amount>0 or action=="HEAL") and ("  "..amount) or ""))
end
function E.UNIT_COMBAT(unit,action,flag,amount)
    if M.clean(unit)=="player" then A.hit("UNIT_COMBAT",action,flag,amount) end
end

-- Prefer the actual combat frame, never read another tab by index alone.
-- No invented event times for lines which only contain formatted text.
function A.nativeFrame()
    if type(COMBATLOG)=="table" and type(COMBATLOG.GetNumMessages)=="function" then return COMBATLOG end
    if type(IsCombatLog)=="function" then
        for i=1,math.min(NUM_CHAT_WINDOWS or 10,30) do
            local f=_G["ChatFrame"..i]
            if f and M.read(IsCombatLog,f) then return f end
        end
    end
end
function A.native()
    local f=A.nativeFrame()
    local rows={}
    if not f then
        return rows,"未找到游戏战斗记录，点「战斗」看事件"
    end
    local n=M.read(f.GetNumMessages,f)
    if type(n)~="number" then return rows,"客户端未开放原生记录读取" end
    for i=math.max(1,n-149),n do
        local text=readable(M.read(f.GetMessageInfo,f,i))
        if text then rows[#rows+1]={message=text,seq=i,tag="原生"} end
    end
    return rows,n==0 and "原生记录为空，点「战斗」看事件" or "暂无可读取的战斗文字"
end

local function authored(tag,text,name)
    if name then
        if tag=="首领" or tag=="成就" or tag=="怪物" or tag=="表情" or tag=="动作" then
            local replaced,n=text:gsub("%%s",function() return name end,1)
            if n>0 then return replaced end
        end
        if not text:find(name,1,true) and tag~="动作" then return name.."  "..text end
    end
    return text
end
local channelLabels={
    YOU_JOINED="已加入",YOU_LEFT="已退出",YOU_CHANGED="已切换",YOU_KICKED="已被移出",
    YOU_BANNED="已被禁止加入",BANNED="无法加入",NOT_MEMBER="未加入",WRONG_PASSWORD="密码错误",
    CHANNEL_FULL="频道已满",NOT_MODERATOR="权限不足",MUTED="已被禁言",INVITE="邀请你加入",
    KICKED="被移出",JOINED="加入",LEFT="退出",OWNER_CHANGED="成为频道管理员",
}
local function accept(event,body,peer,language,display,_,_,_,_,base,_,line)
    if M.clean(language)=="Addon" or M.duplicateLine(event,M.clean(line)) then return end
    local text,name=readable(body),readable(peer)
    if event:find("CHAT_MSG_CHANNEL_",1,true) then
        local ch=readable(base) or readable(display)
        if not ch then return end
        local label
        if event=="CHAT_MSG_CHANNEL_NOTICE" or event=="CHAT_MSG_CHANNEL_NOTICE_USER" then
            label=channelLabels[text]
            if text and text:find("^YOU_") then name=nil end
        elseif name then label=event=="CHAT_MSG_CHANNEL_JOIN" and "加入" or "退出" end
        if not label then return end
        add("channel",label,(name and name.."  " or "")..ch,name)
        M.LootFeed:transient("频道",(name and name.." " or "")..label.." ["..ch.."]")
    elseif text then
        local tag=event=="CHAT_MSG_EMOTE" and "表情" or "动作"
        local message=authored(tag,text,name)
        add("emote",tag,message,name)
        M.LootFeed:transient(tag,message)
    end
end
for _,ev in ipairs({"CHAT_MSG_EMOTE","CHAT_MSG_TEXT_EMOTE","CHAT_MSG_CHANNEL_JOIN","CHAT_MSG_CHANNEL_LEAVE","CHAT_MSG_CHANNEL_NOTICE","CHAT_MSG_CHANNEL_NOTICE_USER"}) do
    local key=ev
    E[key]=function(...) accept(key,...) end
end

-- Keep UI failures out of history. The same failure may arrive through
-- both UI and chat, or repeatedly while a key is held.
local lastError,errorAt
local function failure(text,tag)
    if not text or not M.LootFeed:available() or M.Notices.invalidReceipt(text) then return end
    local now=GetTime()
    if lastError==text and now-errorAt<1.5 then return end
    lastError,errorAt=text,now
    M.LootFeed:transient(tag or "错误",text)
end
function E.UI_ERROR_MESSAGE(code,text)
    failure(readable(text) or readable(code))
end
function E.CHAT_MSG_RESTRICTED(text)
    text=readable(text)
    failure(text and not text:match("^%d+$") and text or "当前聊天受限")
end
function E.CHAT_MSG_FILTERED()
    -- Do not re-display a filtered payload as an error.
    failure("消息已被过滤，未发送")
end
function E.CHAT_MSG_IGNORED(_,peer)
    local name=readable(peer)
    failure(name and (name.." 已屏蔽你的消息") or "消息已被对方屏蔽","已屏蔽")
end

-- When the client has no appearance chat group, use a concrete unlock.
-- A generic collection refresh (e.g. on login) is not a new acquisition.
function E.TRANSMOG_COLLECTION_SOURCE_ADDED(source)
    source=M.clean(source)
    if type(source)~="number" or source<=0 or not M.LootFeed:available() then return end
    local info=M.read(C_TransmogCollection and C_TransmogCollection.GetSourceInfo,source)
    local link
    if type(info)=="table" then
        link=readable(info.itemLink)
        local id=M.clean(info.itemID)
        if not link and type(id)=="number" then
            local _,item=M.read(C_Item and C_Item.GetItemInfo or GetItemInfo,id)
            link=readable(item)
        end
    end
    M.LootFeed:transient("外观",link and ("已收藏外观 "..link) or "已解锁新外观")
end
function A.onNotice(m)
    if m.topic=="首领" or m.topic=="战斗" then
        combat(m.topic,A.body(m))
        local rows=A.lists.combat
        rows[#rows].noticeKey=m.topic
    end
end
function A.body(m)
    if m.actor then return authored(m.topic,m.message,m.actor) end
    return m.message
end

-- Keep the original message, including all links. PLAYER_LEVEL_UP supplies
-- only the level, so wait for the native level announcement before fallback.
function A.systemLine(body)
    local n=body:match("你.-升.-(%d+)%s*级") or body:match("你.-达到.-(%d+)%s*级")
        or body:match("You have reached level%s+(%d+)")
    if n then A.lastLevel,A.lastLevelText=tonumber(n),GetTime() return "等级" end
    if body:find("上线了",1,true) or body:find("下线了",1,true)
        or body:find("离开状态",1,true) or body:find("勿扰状态",1,true)
        or body:find("has come online",1,true) or body:find("has gone offline",1,true) then
        A.track("status")
        return "状态"
    end
end
function E.PLAYER_LEVEL_UP(level)
    level=M.clean(level)
    if type(level)~="number" or level<1 then return end
    local at=GetTime()
    C_Timer.After(1,function()
        if A.lastLevel~=level or A.lastLevelText<at-1 then M.levelNotice(level) end
    end)
end
function A.track(name)
    A.counts[name]=(A.counts[name] or 0)+1
end
local appearanceCheck={"外观收藏",rule="外观"}
-- The audit distinguishes listening to an event from displaying it in
-- the feed. The counter is for observations this session, never a balance.
local checks={
    {"普通文字","CHAT_MSG_SAY","CHAT_MSG_YELL","CHAT_MSG_CHANNEL","CHAT_MSG_GUILD","CHAT_MSG_PARTY","CHAT_MSG_RAID",page="会话"},
    {"角色私聊","CHAT_MSG_WHISPER","CHAT_MSG_WHISPER_INFORM",page="会话"},
    {"战网私聊","CHAT_MSG_BN_WHISPER","CHAT_MSG_BN_WHISPER_INFORM",page="会话"},
    {"装备及物品","item"},{"法术","spell"},{"任务","quest"},{"成就","achievement"},
    {"金币收支","PLAYER_MONEY",rule="MONEY"},
    {"金钱拾取原文","CHAT_MSG_MONEY",rule="MONEY"},
    {"货币","CHAT_MSG_CURRENCY",rule="CURRENCY"},{"物品拾取","CHAT_MSG_LOOT",rule="LOOT"},
    {"掉落窗口","LOOT_READY","LOOT_OPENED","START_LOOT_ROLL",rule="PREVIEW"},
    {"掷骰结果","roll",rule="ROLL"},{"系统提示","CHAT_MSG_SYSTEM",rule="系统"},{"等级","PLAYER_LEVEL_UP",rule="等级"},
    {"经验","CHAT_MSG_COMBAT_XP_GAIN",rule="经验"},{"技能","CHAT_MSG_SKILL",rule="技能"},
    {"专业制造","CHAT_MSG_TRADESKILLS",rule="专业"},
    {"声望","CHAT_MSG_COMBAT_FACTION_CHANGE",rule="声望"},{"荣誉","CHAT_MSG_COMBAT_HONOR_GAIN",rule="荣誉"},
    {"成就通知","CHAT_MSG_ACHIEVEMENT","CHAT_MSG_GUILD_ACHIEVEMENT",rule="成就"},
    {"首领通告","CHAT_MSG_RAID_BOSS_EMOTE","CHAT_MSG_RAID_BOSS_WHISPER",rule="首领"},
    {"战斗通知","CHAT_MSG_COMBAT_MISC_INFO",rule="战斗"},
    {"战斗进退","PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED",page="战斗页"},
    {"受击及治疗","UNIT_COMBAT","COMBAT_TEXT_UPDATE",page="战斗页"},
    {"本人施法","UNIT_SPELLCAST_SUCCEEDED",page="战斗页"},
    {"频道进退","CHAT_MSG_CHANNEL_NOTICE","CHAT_MSG_CHANNEL_JOIN","CHAT_MSG_CHANNEL_LEAVE","CHAT_MSG_CHANNEL_NOTICE_USER",page="滚动"},
    {"玩家状态","status",rule="状态"},
    {"离开及勿扰","CHAT_MSG_AFK","CHAT_MSG_DND",rule="状态"},{"表情","CHAT_MSG_EMOTE","CHAT_MSG_TEXT_EMOTE",page="滚动"},
    {"错误及屏蔽","CHAT_MSG_RESTRICTED","CHAT_MSG_FILTERED","CHAT_MSG_IGNORED","UI_ERROR_MESSAGE",page="滚动"},
    {"战网服务提示","CHAT_MSG_BN_INLINE_TOAST_ALERT","CHAT_MSG_BN_INLINE_TOAST_BROADCAST","CHAT_MSG_BN_INLINE_TOAST_BROADCAST_INFORM",rule="战网"},
    {"信号","CHAT_MSG_PING",rule="信号"},{"目标标记","CHAT_MSG_TARGETICONS",rule="标记"},
    {"正在打开","CHAT_MSG_OPENING",rule="开启"},{"宠物信息","CHAT_MSG_PET_INFO",rule="宠物"},
    appearanceCheck,
    {"怪物信息","CHAT_MSG_MONSTER_SAY","CHAT_MSG_MONSTER_EMOTE","CHAT_MSG_MONSTER_YELL","CHAT_MSG_MONSTER_WHISPER","CHAT_MSG_MONSTER_PARTY",rule="怪物"},
    {"战场消息","CHAT_MSG_BG_SYSTEM_ALLIANCE","CHAT_MSG_BG_SYSTEM_HORDE","CHAT_MSG_BG_SYSTEM_NEUTRAL",rule="战场"},
}
function A.inspect(body)
    if body:find("|H",1,true) then
        for kind in body:gmatch("|H(%a+):") do
            if kind=="item" or kind=="spell" or kind=="quest" or kind=="achievement" then A.track(kind) end
        end
    end
end
function A.audit()
    local rows={}
    for i=#checks,1,-1 do
        local c=checks[i]
        local count,available=0,0
        for j=2,#c do
            local key=c[j]
            local parsed=key=="roll" or key=="status"
            if A.registered[key] or (parsed and A.registered.CHAT_MSG_SYSTEM)
                or (not parsed and key:match("^%l")) then available=available+1 end
            count=count+(A.counts[key] or 0)
        end
        local mode=c.rule and M.Notices.mode(c.rule)
        local status=c.page or (mode and "滚动") or "链接"
        if mode==0 then status="已关"
        elseif available==0 then status="不可用"
        elseif c[2]=="PLAYER_MONEY" and not M.Loot.hasBalance() then status="待读取"
        elseif mode==1 then status="仅记录"
        elseif status=="滚动" and not M.LootFeed:available() then status=mode and "仅记录" or "已关"
        elseif available<#c-1 then status="部分" end
        local detail="检测 "..count.." 次"
        if c[2]=="PLAYER_MONEY" then
            detail="收 "..(A.counts.moneyIn or 0).." 笔  支 "..(A.counts.moneyOut or 0).." 笔"
        end
        rows[#rows+1]={seq=#rows+1,tag=status,message=c[1].."  ·  "..detail}
    end
    return rows
end
function A.register(listen,appearance)
    if appearance and #appearance>0 then
        for _,name in ipairs(appearance) do appearanceCheck[#appearanceCheck+1]=name end
        E.TRANSMOG_COLLECTION_SOURCE_ADDED=nil
    else
        appearanceCheck[2]="TRANSMOG_COLLECTION_SOURCE_ADDED"
    end
    for event in pairs(E) do
        if event~="CHAT_MSG_CHANNEL_NOTICE" and not M.Loot.events[event] then listen(event) end
    end
end
