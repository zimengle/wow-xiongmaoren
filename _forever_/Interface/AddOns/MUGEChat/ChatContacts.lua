local _, M = ...
local roleName={TANK="坦克",HEALER="治疗",DAMAGER="输出"}

function M.unitName(unit)
    local name=M.read(GetUnitName,unit,true)
    if name and name~="" then return M.fullCharacter(name) end
    local first,last=M.read(UnitName,unit)
    if not first or first=="" then return end
    if last and last~="" and not first:find(" ",1,true) and last:lower()~=M.realm then
        return first.." "..last
    end
    return first
end

function M.roster()
    local units={}
    local function unit(token)
        local name=M.unitName(token)
        if not name then return end
        local label,class=M.read(UnitClass,token)
        local role=roleName[M.read(UnitGroupRolesAssigned,token)]
        local online=M.read(UnitIsConnected,token)
        local level=M.read(UnitLevel,token)
        if level and level<=0 then level=nil end
        local detail=(level and level.." " or "")..(label or "")..(role and " "..role or "")
        detail=detail..(online==true and " 在线" or online==false and " 离线" or "")
        units[M.key(name)]={name=name,class=class,level=level,detail=detail}
    end
    unit("player")
    if M.read(IsInRaid) then
        for i=1,M.read(GetNumGroupMembers) or 0 do unit("raid"..i) end
    else
        for i=1,M.read(GetNumSubgroupMembers) or 0 do unit("party"..i) end
    end
    M.units=units
end

function M.addBattleFriend()
    if not M.read(InCombatLockdown) and type(AddFriendFrame_Show)=="function"
        and (not FriendsFrameAddFriendButton or M.read(FriendsFrameAddFriendButton.IsEnabled,FriendsFrameAddFriendButton)~=false)
        and pcall(AddFriendFrame_Show) then return end
    M.ui.status:SetText("请在游戏好友面板中添加战网好友")
end

function M.people(groupOnly,term,battleOnly)
    local people,seen={},{}
    local function add(p)
        if not p.name or p.name=="" then return end
        local k=p.listKey or M.key(p.name)
        if seen[k] or not (M.matches(p.name,term) or p.bnet and M.matches(p.tag,term)) then return end
        seen[k]=true
        people[#people+1]=p
    end
    if groupOnly and M.Groups.active(M.current()) then
        local g=M.current().group
        for _,name in ipairs(M.Groups.names(M.current())) do
            local person=M.units[M.key(name)]
            add({name=name,remote=M.remoteRealm(name),class=person and person.class,detail=M.key(name)==M.key(g.owner) and "群主" or "群成员"})
        end
        return people
    end
    if not groupOnly then
        local entries=M.bnetList()
        for _,p in pairs(entries) do if not p.locked or battleOnly then add(p) end end
    end
    if not battleOnly and (groupOnly or M.read(IsInGroup)) then
        for _,p in pairs(M.units) do
            if M.read(IsInGroup) then add(p) end
        end
    end
    if not groupOnly and not battleOnly then
        local f=C_FriendList
        for i=1,M.read(f and f.GetNumFriends) or 0 do
            local info=M.read(f.GetFriendInfoByIndex,i)
            if info then
                local connected=M.clean(info.connected)
                add({name=M.clean(info.name),detail=connected and "游戏好友 · 在线" or "游戏好友"})
            end
        end
        for _,t in pairs(M.db.threads) do
            if t.kind=="WHISPER" and not t.bn and not M.remoteRealm(t.name) and (#t.messages==0 or #t.messages~=t.adCount) then add({name=t.name,class=t.class,detail="最近私聊"}) end
        end
    end
    table.sort(people,function(a,b)
        if (not a.locked)~=(not b.locked) then return not a.locked end
        if a.name==b.name then return (a.listKey or "")<(b.listKey or "") end
        return a.name<b.name
    end)
    return people
end

local function sortThreads(a,b)
    if (not not a.pinned)~=(not not b.pinned) then return a.pinned==true end
    local ar,br=M.Live.recent(a),M.Live.recent(b)
    if ar~=br then return ar>br end
    if (a.seq or 0)~=(b.seq or 0) then return (a.seq or 0)>(b.seq or 0) end
    if (a.rank or 99)~=(b.rank or 99) then return (a.rank or 99)<(b.rank or 99) end
    return a.id<b.id
end

function M.listItems(term)
    local mode=M.mode
    if mode=="contacts" or mode=="members" then return M.people(mode=="members",term,mode=="contacts" and M.battleOnly) end
    local items={}
    for _,t in pairs(M.db.threads) do
        local match=mode=="chat" or mode=="clubs" and M.Groups.active(t) or mode=="whispers" and t.kind=="WHISPER" and (not M.bnOnly or t.bn)
            or mode=="stars" and M.hasStar(t) or mode=="bell" and M.Live.unread(t)>0
            or mode=="raid" and (t.kind=="RAID" or t.kind=="INSTANCE_CHAT")
            or mode=="party" and t.kind=="PARTY"
            or mode=="guild" and (t.kind=="GUILD" or t.kind=="OFFICER")
        if t.kind=="WHISPER" and not t.pinned and t.id~=M.active and #t.messages>0 and #t.messages==t.adCount and not M.Live.latest(t) then match=false end
        if match and (M.matches(t.name,term) or M.matches(M.chatTitle(t),term) or M.matches(t.desc,term) or M.matches(t.kind,term)) then
            items[#items+1]=t
        end
    end
    local inbox=M.Live.inbox
    if M.Live.latest(inbox) and (mode=="chat" or mode=="whispers" and (not M.bnOnly or M.Live.latestPrivate("bn")) or mode=="bell" and M.Live.unread(inbox)>0)
        and (M.matches(inbox.name,term) or M.matches(inbox.desc,term)) then items[#items+1]=inbox end
    table.sort(items,sortThreads)
    return items
end
