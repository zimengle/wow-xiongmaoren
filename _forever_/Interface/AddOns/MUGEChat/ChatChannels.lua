local _, M = ...
local basic={
    {"RAID","团队聊天","raid","团队及领袖消息"},
    {"PARTY","小队聊天","party","当前小队"},
    {"GUILD","公会频道","guild","公会成员"},
    {"OFFICER","官员频道","guild","需要公会官员权限"},
    {"SAY","说","chat","附近的玩家"},
    {"YELL","喊","volume","附近较大范围内的玩家"},
    {"INSTANCE_CHAT","副本队伍","raid","自动匹配的队伍"},
    {"SYSTEM","系统","bell","游戏通知 · 只读"},
}
local kinds={
    {"综合","综合","綜合","general"},{"交易","交易","trade"},
    {"世界","世界","world"},{"寻求组队","寻求组队","尋求組隊","lookingforgroup"}
}
local function kindOf(name)
    if M.groupName(name) then return "自定义" end
    for _,group in ipairs(kinds) do
        for i=2,#group do
            if M.matches(name,group[i]) then return group[1] end
        end
    end
    return "自定义"
end
M.channelCategory=kindOf

-- Forever's public channel event may include a language and layer suffix
-- that is absent from GetChannelList, e.g. 交易 - 中文（简体） 7.
-- Never strip suffixes from arbitrary player-created channel names.
local public={["交易"]=true,["综合"]=true,["綜合"]=true,["寻求组队"]=true,
    ["尋求組隊"]=true,["世界"]=true,["世界频道"]=true,["本地防务"]=true,
    ["世界防务"]=true,["组队"]=true,["大脚世界频道"]=true}
local function sameChannel(a,b)
    if type(a)~="string" or type(b)~="string" then return false end
    if a:lower()==b:lower() then return true end
    if #a>#b then a,b=b,a end
    if not public[a] or b:sub(1,#a)~=a then return false end
    -- In Forever the layer may be the only suffix (e.g. 寻求组队 7).
    local suffix=b:sub(#a+1)
    return suffix:match("^%s*%-%s*.+")~=nil or suffix:match("^%s+%d+$")~=nil
end

function M.initChannels()
    for i,def in ipairs(basic) do
        local t=M.thread(def[1],def[2],def[1])
        t.icon,t.desc,t.rank=def[3],def[4],i+1
    end
    M.ensureWorld()
    M.scanChannels(true)
    M.trim()
end

local function reconcile()
    -- The login event can precede the channel list. Retry on a roster change.
    local merged=false
    for _,t in pairs(M.db.threads) do
        if t.kind=="CHANNEL" and not M.joined[t.id] and not M.drafts[t.id]
            and not (M.ui.root and t.id==M.active and M.ui.input:GetText()~="")
            and not (M.Overlay.selected and M.Overlay.selected.entry.t==t) then
            local into
            if M.worldName(t.name) and t.name~=M.ChannelBar.world then
                into=M.db.threads["ch:"..M.ChannelBar.world]
            else
                for id in pairs(M.joined) do
                    local live=M.db.threads[id]
                    if #live.name<#t.name and sameChannel(t.name,live.name) then
                        into=live
                        break
                    end
                end
            end
            if into then
                M.Overlay:clear(t.id)
                M.mergeThread(t,into)
                merged=true
            end
        end
    end
    if merged then M.trim() M.redraw=true end
end

local function channel(name)
    if type(name)~="string" or name=="" or #name>200 then return end
    local t=M.thread("ch:"..name:lower(),name,"CHANNEL")
    if not t then return end
    local kind=kindOf(name)
    t.desc,t.icon=kind.."频道","chat"
    if M.groupName(name) then t.desc,t.icon="群聊 · 游戏自定义频道","party" end
    t.rank=kind=="综合" and 1 or kind=="世界" and 6 or kind=="交易" and 7 or 12
    return t
end

function M.ensureWorld()
    return channel(M.ChannelBar.world)
end

-- A trailing number belongs to the layer, not the native /channel shortcut.
function M.worldName(name)
    local base=M.ChannelBar.world
    return type(name)=="string" and (name==base or name:match("^"..base.."%s+%d+$")~=nil)
end

-- Match the exact incoming name as well as the registered base. Neither
-- the zone channel ID nor the digits in a channel name are a local ID.
local function channelInfo(key)
    if key==nil then return end
    local info=M.read(C_ChatInfo and C_ChatInfo.GetChannelInfoFromIdentifier,tostring(key))
    if type(info)=="table" then
        return tonumber(M.clean(info.localID)),M.clean(info.name),M.clean(info.instanceID),M.clean(info.zoneChannelID)
    end
end

local function liveLayer(byNumber,disabled,hint)
    if not hint or hint.slot~=disabled or GetTime()-hint.time>180 or not hint.base or hint.base==M.ChannelBar.world then return end
    local id,label=M.read(GetChannelName,hint.base)
    local modern,full=channelInfo(hint.base)
    id=tonumber(id)
    if id and id>0 then
        if label~=hint.base or (modern and modern>0 and (modern~=id or full~=label)) then return end
    elseif modern and modern>0 and full==hint.base then id=modern
    else return end
    if id==disabled or byNumber[id] or (hint.number and id~=hint.number) then return end
    local rev,name=M.read(GetChannelName,id)
    if tonumber(rev)==id and name==hint.base then return id end
end

local function checkWorld(byNumber,byId,inactiveNumber)
    local base=M.ChannelBar.world
    local id="ch:"..base
    local listed=byId[id]
    M.worldIssue=nil
    M.worldInactive=inactiveNumber
    if listed then byNumber[listed],byId[id]=nil,nil end
    if not GetChannelName then return end
    local exact,expanded=M.read(GetChannelName,base)
    exact=tonumber(exact)
    local named=exact and exact>0 and M.worldName(expanded) and exact or nil
    local hint=M.worldHint
    local incoming=hint and hint.number
    local n=listed or named or incoming or inactiveNumber
    M.worldLookup=named
    M.worldReverse=nil
    M.worldRecovered=nil
    -- Once the stale row has gone, a fresh list can confirm a new join
    -- even on clients that do not emit YOU_JOINED.
    if not n then M.ChannelBar.worldRejected=nil return end
    local actual,name=M.read(GetChannelName,n)
    M.worldReverse=tonumber(actual)==n and M.worldName(name) and n or nil
    if M.ChannelBar.worldRejected then return end
    local probe=M.ChannelBar.layerProbe
    if probe and name==probe.name and (probe.verified~=n or probe.zone~=M.worldZone) then
        M.worldReverse=nil
        return
    end
    if listed and inactiveNumber and listed~=inactiveNumber and name~=base then
        -- A temporary namesake can outlive a UI reload. Require an actual
        -- numbered message before treating that additional slot as live.
        local event=M.worldEvent
        local _,_,_,zone=channelInfo(n)
        if not event or event.index~=listed or event.base~=name or (zone and zone~=M.worldZone) then
            M.worldReverse=nil
            return
        end
    end
    -- A stale base entry can coexist with a working, fully qualified entry.
    -- Prefer the latter only when its numeric reverse lookup agrees.
    if inactiveNumber and not M.worldReverse and not listed then
        local live=liveLayer(byNumber,inactiveNumber,hint)
        if live and (not probe or (probe.verified==live and probe.zone==M.worldZone)) and M.ensureWorld() then
            M.worldReverse,M.worldRecovered=live,true
            byNumber[live],byId[id]=id,live
            return
        end
    end
    if (byNumber[n] and byNumber[n]~=id) or (listed and named and listed~=named and named~=inactiveNumber)
        or (tonumber(actual)==n and name and not M.worldName(name)) then
        M.worldHint=nil
        M.worldIssue="频道编号冲突，请稍后重试"
        return
    end
    if not M.worldReverse then return end
    if inactiveNumber and not listed then
        -- Require traffic observed *after* this slot went inactive, not an
        -- old successful lookup cached before a reload or zone transition.
        if not hint or hint.slot~=inactiveNumber or (incoming and incoming~=n)
            or (not incoming and (named~=n or n~=inactiveNumber)) then return end
        M.worldRecovered=true
    elseif listed then
        M.worldHint=nil
    end
    if M.ensureWorld() then byNumber[n],byId[id]=id,n end
end


-- The chat roster can be collapsed or unavailable on some clients. Only
-- show a number reported for this exact channel, never a category total.
local function worldMembers(n)
    if not n or type(GetChannelDisplayInfo)~="function" then return end
    local rows=M.read(GetNumDisplayChannels)
    if type(rows)~="number" then return end
    for i=1,math.min(64,rows) do
        local ok,name,header,_,number,count,active=pcall(GetChannelDisplayInfo,i)
        if ok and M.clean(header)==false and M.clean(number)==n and M.clean(active)~=false
            and sameChannel(M.clean(name),M.ChannelBar.world) then
            count=M.clean(count)
            if type(count)=="number" and count>0 then return count end
        end
    end
end

-- Keep channel numbers session-local. Never reuse a number from SavedVariables.
function M.scanChannels(merge)
    local byNumber,byId={},{}
    local inactiveNumber,duplicateWorld
    local function add(n,name,disabled)
        n=tonumber(M.clean(n))
        name=M.clean(name)
        if not n or n<1 or not name then return end
        if M.worldName(name) then
            name=M.ChannelBar.world
            if M.clean(disabled)==true then inactiveNumber=n end
        end
        if M.clean(disabled)==true then return end
        local t=channel(name)
        if t then
            if name==M.ChannelBar.world and byId[t.id] and byId[t.id]~=n then duplicateWorld=true end
            byNumber[n],byId[t.id]=t.id,n
        end
    end
    local ok,values=pcall(function() return {GetChannelList()} end)
    if ok and #values>0 then
        local step=type(M.clean(values[3]))=="number" and 2 or 3
        for i=1,#values,step do add(values[i],values[i+1],step==3 and values[i+2]) end
    elseif GetChannelName then
        for i=1,20 do
            local n,name=M.read(GetChannelName,i)
            if n==i then add(n,name) end
        end
    end
    if duplicateWorld then
        local id="ch:"..M.ChannelBar.world
        for n,key in pairs(byNumber) do if key==id then byNumber[n]=nil end end
        byId[id]=nil
        M.worldIssue="发现多个大脚世界编号，已暂停发送"
        M.worldReverse,M.worldRecovered,M.worldInactive=nil,nil,inactiveNumber
    else
        checkWorld(byNumber,byId,inactiveNumber)
    end
    M.worldMembers=worldMembers(byId["ch:"..M.ChannelBar.world])
    M.joined,M.byNumber=byId,byNumber
    if merge then reconcile() end
    M.checkNativeChannel()
    M.ChannelBar:refresh()
    local p=M.ui.dialog
    if p and p.worldDiag and p:IsVisible() then M.updateWorldDiag() end
end

function M.fromChannel(index,base,display,zone,displayOnly)
    local n=tonumber(index)
    local id=n and M.byNumber[n]
    local t=id and M.db.threads[id]
    local name=type(base)=="string" and base~="" and base or nil
    if not name and type(display)=="string" then
        name=display:gsub("^%s*%d+%.%s*",""):match("^%s*(.-)%s*$")
    end
    -- A transfer can reuse a slot before the UI gets CHANNEL_UI_UPDATE.
    -- With neither name available require a fresh reverse lookup.
    if not name or name=="" then
        if not n or n<=0 then return end
        local actual,label=M.read(GetChannelName,n)
        if tonumber(actual)~=n or type(label)~="string" or label=="" then return end
        name,displayOnly=label,true
    end
    M.lastChannel={index=n,base=name,zoneName=display}
    -- Incoming packets can still be delivered on a layer while the global
    -- list marks the base row inactive. Reading does not grant write access.
    if not M.worldName(name) and sameChannel(M.ChannelBar.world,name) then
        -- Match a decorated public label while the roster is rebuilding.
        -- Never redirect a known custom channel or authorize a send by suffix.
        local exact=M.db.threads["ch:"..name:lower()]
        if exact and M.joined[exact.id] then return exact end
        local suffix=name:match("^.-%s+%-%s+(.+)$")
        if suffix then suffix=suffix:gsub("%s+%d+$","") end
        if (t and t.name==M.ChannelBar.world) or (suffix and
            (suffix=="中文（简体）" or suffix==M.read(GetRealZoneText)
                or suffix==M.read(GetZoneText) or suffix==M.read(GetInstanceInfo))) then
            return M.ensureWorld()
        end
    end
    if M.worldName(name) then
        local world=M.ensureWorld()
        if displayOnly then return world end
        M.worldEvent=M.lastChannel
        M.worldZone=zone
        local probe=M.ChannelBar.layerProbe
        if probe and probe.name==name and probe.zone==zone and n and n>0 and probe.verified~=n then
            probe.verified=n
            M.worldCheckAt=nil
        end
        if world and (not M.joined[world.id] or M.worldRecovered) and not M.ChannelBar.worldRejected then
            local printed=type(display)=="string" and tonumber(display:match("^(%d+)%.")) or nil
            if printed==0 then printed=nil end
            local number=n and n>0 and n or printed
            if not printed or not number or printed==number then
                M.worldHint={number=number,slot=M.worldInactive,time=GetTime(),base=name}
            else M.worldHint=nil end
        end
        M.worldLayer=name:match("%s+(%d+)$")
        local p=M.ui.dialog
        local diagnose=p and p.worldDiag and p:IsVisible()
        if world and (not M.joined[world.id] or diagnose or M.worldRecovered) and GetTime()>=(M.worldCheckAt or 0) then
            M.worldCheckAt=GetTime()+5
            M.queueChannelScan()
        end
        return world
    end
    if t and (not name or sameChannel(t.name,name)) then return t end
    if name then
        for liveId in pairs(M.joined) do
            local live=M.db.threads[liveId]
            if sameChannel(live.name,name) and (not n or n==0 or M.joined[liveId]==n) then return live end
        end
    end
    if name and name~="" then return channel(name) end
end

-- Read-only comparison between Forever's channel list, display roster,
-- incoming channel event and live name lookups. No message body or sender.
local function worldRows()
    local key=M.ChannelBar.world
    local event=M.worldEvent or {}
    local active=M.joined["ch:"..key]
    local slot=active or M.worldInactive
    local function probe(k)
        if not k then return "—" end
        local n,name=M.read(GetChannelName,k)
        local m,full,instance,zone=channelInfo(k)
        local function show(id,label)
            return tostring(id or "-")..(label and not M.worldName(label) and "!" or "")
        end
        return show(n,name).." / "..show(m,full).."  实例 "..tostring(instance or "-").." 区 "..tostring(zone or "-")
    end
    local roster={}
    for i=1,math.min(64,M.read(GetNumDisplayChannels) or 0) do
        local ok,name,header,_,n,count,on=pcall(GetChannelDisplayInfo,i)
        if ok and M.worldName(M.clean(name)) and M.clean(header)==false then
            roster[#roster+1]="#"..tostring(M.clean(n)).."  "..tostring(M.clean(on)).."  "..tostring(M.clean(count)).." 人"
        end
    end
    return {
        "大脚世界  ·  列表 #"..tostring(slot or "—")..(active and " 已启用" or M.worldInactive and " 未激活" or " 缺失"),
        (event.base or "暂无新消息").."  ·  来信 "..tostring(event.index or "—").." 区 "..tostring(M.worldZone or "—"),
        "基础名  "..probe(key),
        "来信名  "..probe(event.base),
        "编号  "..probe(slot),
        "斜杠  "..probe(slot and tostring(slot)),
        (#roster>0 and table.concat(roster," / ") or "无成员表").."  ·  "..(M.ChannelBar.worldNotice or "无频道通知"),
    }
end

function M.updateWorldDiag()
    -- Only repaint the visible values. Never reopen a dialog or change focus.
    for i,value in ipairs(worldRows()) do
        local b=M.ui.dialog.rows[i][1]
        b.text:SetText(value)
        b.tip=value
    end
end

function M.worldDiag()
    M.scanChannels()
    M.popup("diag",worldRows())
    M.ui.dialog.worldDiag=true
end

function M.private(name)
    name=M.fullCharacter(name)
    if not name or name=="" or #name>120 or name:find("[|/%c]") or M.invalidRoute(name) then return end
    local t=M.thread("dm:"..M.key(name),name,"WHISPER")
    if t then t.desc="私聊 · 仅对方可见" end
    return t
end

function M.whisper(name)
    local t=M.private(name:match("^%s*(.-)%s*$"))
    if not t then M.ui.status:SetText("请核对玩家全名") return end
    M.ui.search:SetText("")
    M.listOffset=0
    t.recent=time()
    if not M.select(t.id,"whispers") then return end
    M.focusInput()
end

function M.memberCount(t)
    if M.Groups.active(t) then return "  ("..#M.Groups.names(t)..")" end
    local n
    if t.kind=="CHANNEL" and t.name==M.ChannelBar.world then n=M.worldMembers
    elseif t.kind=="RAID" and M.read(IsInRaid) then n=M.read(GetNumGroupMembers)
    elseif t.kind=="PARTY" and M.read(IsInGroup) then n=(M.read(GetNumSubgroupMembers) or 0)+1
    elseif t.kind=="GUILD" then n=M.read(GetNumGuildMembers) end
    return n and n>0 and ("  ("..n..")") or ""
end

function M.description(t)
    if t.kind=="WHISPER" and M.remoteRealm(t.name) then return "战网群聊邀请 · 点击卡片查看" end
    if t.kind=="GROUP" then return t.group.closed or ("邀请制 · 群主 "..t.group.owner.." 需在线") end
    if t.kind=="CHANNEL" then
        if t.name==M.ChannelBar.world then
            local n=M.joined[t.id]
            if M.Live.latest(t) then
                local stat=M.Live.stats.world
                return (n and "#"..n.."  ·  " or "").."本场临时消息 "..(stat and stat.live or 0).." 条  ·  仅供查看"
            end
            if n then return "#"..n..(M.worldRecovered and "  ·  原生频道" or "  ·  已加入").."  ·  本次收到 "..(M.worldReceived or 0).." 条" end
            if M.worldIssue then return M.worldIssue end
            if M.ChannelBar.pending and M.ChannelBar.pending.name==t.name then
                return M.ChannelBar.pending.layer and "等待带编号的大脚世界来信" or "正在加入，等待游戏确认…"
            end
            if M.ChannelBar.joinStatus and not M.ChannelBar.joinStatus:find("/join",1,true) then
                return M.ChannelBar.joinStatus
            end
            if (M.worldReceived or 0)>0 then
                if M.ChannelBar.worldRejected then return "游戏提示未加入，草稿已保留" end
                if M.ChannelBar:canReconnect() then return "频道 #"..M.worldInactive.." 未启用，点击修复频道" end
                return ("列表 %s · 来信 %s · 查询 %s/%s"):format(M.worldInactive or "—",
                    M.worldHint and M.worldHint.number or "—",M.worldLookup or "—",M.worldReverse or "—")
            end
            return M.ChannelBar.joinStatus or (M.worldInactive and "频道未激活 · 点击重新加入" or "未加入 · 点击加入频道")
        end
        if M.groupName(t.name) and M.ChannelBar.pending and M.ChannelBar.pending.name==t.name then
            return "群聊 · 等待游戏确认加入"
        end
        if M.groupName(t.name) then
            return "公开频道 · "..(M.joined[t.id] and "#"..M.joined[t.id].."  ·  " or "未加入 · ")..t.name..(t.groupRemark and " · 本人备注" or "")
        end
        return (M.joined[t.id] and "#"..M.joined[t.id].."  " or "未加入 · ")..t.desc
    end
    return t.desc
end

function M.target(t)
    if t.bn then return M.BN.target(t) end
    if t.kind=="GROUP" then return nil,"邀请制群聊只走插件消息" end
    local k=t.kind
    if k=="WHISPER" and M.invalidRoute(t.name) then return nil,"无效的角色名，请重新选择玩家" end
    if k=="WHISPER" and M.remoteRealm(t.name) then return nil,"战网邀请请点卡片，私聊请用战网" end
    if k=="WHISPER" then return k,t.name end
    if k=="CHANNEL" then
        M.scanChannels()
        local n=M.joined[t.id]
        if not n then return nil,"当前未加入该频道" end
        if GetChannelName then
            local actual,name=M.read(GetChannelName,n)
            if M.groupName(t.name) and (tonumber(actual)~=n or not sameChannel(name,t.name)) then
                return nil,"群聊编号已变化，请重新选择"
            end
            if tonumber(actual)~=n or not sameChannel(name,t.name) then
                -- Confirm by exact base name when the server decorates a channel
                -- differently. Both lookups must identify the same live number.
                local exact,expanded=M.read(GetChannelName,t.name)
                if tonumber(actual)~=n or tonumber(exact)~=n or type(name)~="string"
                    or not (sameChannel(expanded,t.name) or (name==expanded and name:sub(1,#t.name)==t.name)) then
                    return nil,("频道不匹配  #%s %s / #%s %s"):format(n,t.name,tostring(actual or "?"),tostring(name or "?"))
                end
            end
        end
        return k,n
    end
    if k=="SYSTEM" then return nil,"系统消息只读" end
    if k=="RAID" and not M.read(IsInRaid) then return nil,"当前不在团队中" end
    if k=="PARTY" and not M.read(IsInGroup) then return nil,"当前没有小队" end
    if k=="INSTANCE_CHAT" and (not LE_PARTY_CATEGORY_INSTANCE or not M.read(IsInGroup,LE_PARTY_CATEGORY_INSTANCE)) then
        return nil,"当前不在副本队伍中"
    end
    if (k=="GUILD" or k=="OFFICER") and not M.read(IsInGuild) then return nil,"当前没有公会" end
    for _,def in ipairs(basic) do if k==def[1] then return k end end
    return nil,"无法确定频道"
end
